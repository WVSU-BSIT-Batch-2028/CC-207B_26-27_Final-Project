import { defineField, defineType } from 'sanity'

export const categoryType = defineType({
  name: 'category',
  title: 'Category',
  type: 'document',

  fields: [
    defineField({
      name: 'demoSeed',
      type: 'string',
      hidden: true,
      readOnly: true,
      description: 'Identifies fictional sample records for repeatable demo imports.',
    }),
    defineField({
      name: 'name',
      title: 'Category Name',
      type: 'string',
      validation: (Rule) => Rule.required().min(1),
    }),

    defineField({
      name: 'description',
      title: 'Description',
      type: 'string',
    }),
    defineField({
      name: 'image',
      title: 'Category photo',
      type: 'image',
      options: {hotspot: true},
      description: 'Shown in the circular category tiles on Home. Upload a square food photo with the subject centered and room around the edges. Use your own or licensed photos.',
      fields: [
        defineField({
          name: 'alt',
          title: 'Photo description',
          type: 'string',
          validation: (Rule) => Rule.required().warning('Describe the food pictured.'),
        }),
      ],
    }),
  ],

  preview: {
    select: {
      title: 'name',
      subtitle: 'description',
      media: 'image',
    },
  },
})
