import { defineArrayMember, defineField, defineType } from 'sanity'

const allergens = ['milk', 'eggs', 'peanuts', 'fish', 'shellfish', 'wheat', 'gluten', 'soy', 'sesame', 'tree_nuts']

export const foodItemType = defineType({
  name: 'foodItem',
  title: 'Food Item',
  type: 'document',

  groups: [
    { name: 'content', title: 'Food Information', default: true },
    { name: 'details', title: 'Business & Category' },
    { name: 'nutrition', title: 'Nutrition' },
    { name: 'safety', title: 'Ingredients & Allergens' },
    { name: 'localization', title: 'Localization' },
  ],

  fields: [
    defineField({
      name: 'demoSeed',
      type: 'string',
      hidden: true,
      readOnly: true,
      description: 'Identifies fictional sample records for repeatable demo imports.',
    }),
    // FOOD INFORMATION
    defineField({
      name: 'name',
      title: 'Food Name',
      type: 'string',
      group: 'content',
      validation: (Rule) => Rule.required().min(1),
    }),

    defineField({
      name: 'description',
      title: 'Description',
      type: 'text',
      group: 'content',
    }),

    defineField({
      name: 'price',
      title: 'Price',
      type: 'number',
      group: 'content',
      validation: (Rule) => Rule.required().min(0).precision(2),
    }),

    defineField({
      name: 'isAvailable',
      title: 'Available',
      type: 'boolean',
      group: 'content',
      initialValue: true,
      validation: (Rule) => Rule.required(),
    }),

    defineField({
      name: 'image',
      title: 'Food Image',
      type: 'image',
      group: 'content',
      options: {
        hotspot: true,
      },
      fields: [defineField({name: 'alt', type: 'string', title: 'Photo description',
        validation: (Rule) => Rule.required().warning('Describe the actual dish in this photo.')} )],
    }),
    defineField({name: 'photoSource', title: 'Photo source or photographer', type: 'string', group: 'content',
      description: 'Use a photo of this actual listing, taken by your group or supplied with permission.'}),
    defineField({name: 'photoPermission', title: 'Permission to use photo confirmed', type: 'boolean', group: 'content', initialValue: false}),
    defineField({name: 'priceSource', title: 'Price verification source', type: 'text', group: 'details',
      description: 'Menu link or seller confirmation details. Do not include private phone numbers or personal identifiers.'}),
    defineField({name: 'servingHours', title: 'Serving hours', type: 'string', group: 'details',
      description: 'Seller-confirmed days and times, including timezone if relevant. Meal tags alone are not opening hours.'}),

    // BUSINESS AND CATEGORY RELATIONSHIPS
    defineField({
      name: 'business',
      title: 'Business',
      type: 'reference',
      to: [{ type: 'business' }],
      group: 'details',
      validation: (Rule) => Rule.required(),
    }),

    defineField({
      name: 'category',
      title: 'Category',
      type: 'reference',
      to: [{ type: 'category' }],
      group: 'details',
      validation: (Rule) => Rule.required(),
    }),

    defineField({
      name: 'mealTimes', title: 'Suitable Meal Times', type: 'array', group: 'details',
      of: [defineArrayMember({type: 'string', options: {list: ['breakfast', 'lunch', 'dinner', 'snack']}})],
      validation: (Rule) => Rule.unique(),
      description: 'Used by the combined-budget planner. Choose only times supported by this listing.',
    }),
    defineField({
      name: 'lastVerifiedAt', title: 'Seller Last Verified', type: 'datetime', group: 'details',
      description: 'Set after checking price, availability and ingredients with the seller. Do not auto-fill.',
    }),

    defineField({
      name: 'mealType', title: 'Meal type', type: 'string', group: 'details',
      options: {list: [
        {title: 'Main meal', value: 'main'},
        {title: 'Snack', value: 'snack'},
        {title: 'Drink', value: 'drink'},
        {title: 'Side dish', value: 'side'},
        {title: 'Add-on', value: 'addon'},
      ]},
      description: 'Describe what is sold as one listing. Leave blank until known. Main meal does not guarantee fullness or balanced nutrition.',
      validation: (Rule) => Rule.custom(value => !value || ['main', 'snack', 'drink', 'side', 'addon'].includes(value) || 'Select a supported meal type.'),
    }),
    defineField({
      name: 'portionDescription', title: 'Portion details', type: 'string', group: 'details',
      description: 'For example: 1 chicken piece and 1 cup of rice. Record the seller description, not a guessed portion.',
      validation: (Rule) => Rule.max(240),
    }),
    defineField({
      name: 'riceIncluded', title: 'Rice included?', type: 'string', group: 'details',
      options: {list: [{title: 'Yes', value: 'yes'}, {title: 'No', value: 'no'}, {title: 'Unknown', value: 'unknown'}]},
      description: 'Blank means unknown. Do not assume rice is included in the listed price.',
      validation: (Rule) => Rule.custom(value => !value || ['yes', 'no', 'unknown'].includes(value) || 'Select yes, no, or unknown.'),
    }),
    // NUTRITION INFORMATION
    defineField({
      name: 'caloriesKcal',
      title: 'Calories (kcal)',
      type: 'number',
      group: 'nutrition',
      validation: (Rule) => Rule.min(0),
    }),

    defineField({
      name: 'nutritionSource',
      title: 'Nutrition Source',
      type: 'string',
      group: 'nutrition',
    }),

    defineField({
      name: 'ingredients',
      title: 'Ingredients',
      type: 'text',
      group: 'safety',
    }),

    defineField({
      name: 'containsAllergens',
      title: 'Contains Allergens',
      type: 'array',
      of: [defineArrayMember({ type: 'string', options: { list: allergens } })],
      validation: (Rule) => Rule.unique().custom((values) =>
        !values || values.every((v) => allergens.includes(v as string)) || 'Select supported allergen names'),
      group: 'safety',
      initialValue: [],
    }),

    defineField({
      name: 'mayContainAllergens',
      title: 'May Contain Allergens',
      type: 'array',
      of: [defineArrayMember({ type: 'string', options: { list: allergens } })],
      validation: (Rule) => Rule.unique().custom((values) =>
        !values || values.every((v) => allergens.includes(v as string)) || 'Select supported allergen names'),
      group: 'safety',
      initialValue: [],
    }),

    defineField({
      name: 'allergenInfoProvided',
      title: 'Allergen Information Provided by Seller',
      description: 'Seller-reported information is not an independent safety certification.',
      type: 'boolean',
      group: 'safety',
      initialValue: false,
      validation: (Rule) => Rule.custom((value, context) => {
        if (!value) return true
        const doc = context.document
        return (typeof doc?.ingredients === 'string' && doc.ingredients.trim().length > 0 &&
          Array.isArray(doc?.containsAllergens) && Array.isArray(doc?.mayContainAllergens)) ||
          'Provide ingredients and both allergen lists before marking information provided'
      }),
    }),

    defineField({
      name: 'allergenNotes',
      title: 'Allergen Notes',
      type: 'text',
      group: 'safety',
    }),

    // DOCUMENT INTERNATIONALIZATION
    defineField({
      name: 'language',
      title: 'Language',
      type: 'string',
      group: 'localization',
      initialValue: 'en',
      hidden: true,
      readOnly: true,
    }),

  ],

  validation: (Rule) => Rule.custom((doc) => {
    if (!doc || doc.demoSeed) return true
    const missing = []
    if (!doc.image) missing.push('actual food photo')
    if (!doc.photoSource || !doc.photoPermission) missing.push('photo source/permission')
    if (!doc.ingredients) missing.push('ingredients')
    if (!doc.priceSource || !doc.lastVerifiedAt) missing.push('price source and verification date')
    if (!doc.servingHours || !Array.isArray(doc.mealTimes) || !doc.mealTimes.length) missing.push('serving times')
    return missing.length ? `Catalog quality: add ${missing.join(', ')}. Leave unknown details unverified.` : true
  }).warning(),
  preview: {
    select: {
      title: 'name',
      subtitle: 'language',
      media: 'image',
    },
  },
})
